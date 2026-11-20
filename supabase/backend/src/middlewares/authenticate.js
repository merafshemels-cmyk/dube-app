import { supabase } from '../config/supabase.js';
import ApiError from '../utils/ApiError.js';
import asyncHandler from '../utils/asyncHandler.js';

export const authenticate = asyncHandler(async (req, res, next) => {
  const header = req.headers.authorization;

  if (!header || !header.startsWith('Bearer ')) {
    throw new ApiError(401, 'Authentication required. Missing Bearer token.', 'UNAUTHENTICATED');
  }

  const token = header.split(' ')[1];

  const { data, error } = await supabase.auth.getUser(token);

  if (error || !data?.user) {
    throw new ApiError(401, 'Invalid or expired token.', 'INVALID_TOKEN');
  }

  req.user = {
    id: data.user.id,
    phone: data.user.phone,
    email: data.user.email,
  };

  next();
});

export default authenticate;
