import { Router } from 'express';
import { authRateLimiter } from '../middlewares/rateLimiter.js';
import { validate } from '../middlewares/validate.js';
import { authenticate } from '../middlewares/authenticate.js';
import {
  registerSchema,
  loginSchema,
  requestOtpSchema,
  verifyOtpSchema,
  selectRoleSchema,
  updateProfileSchema,
} from '../schemas/authSchema.js';
import {
  register,
  login,
  requestOtp,
  verifyOtp,
  selectRole,
  me,
  updateProfile,
} from '../controllers/authController.js';

const router = Router();

router.post('/register', authRateLimiter, validate(registerSchema), register);
router.post('/login', authRateLimiter, validate(loginSchema), login);
router.post('/otp/send', authRateLimiter, validate(requestOtpSchema), requestOtp);
router.post('/otp/verify', authRateLimiter, validate(verifyOtpSchema), verifyOtp);
router.post('/role', authenticate, validate(selectRoleSchema), selectRole);
router.get('/me', authenticate, me);
router.patch('/me', authenticate, validate(updateProfileSchema), updateProfile);

export default router;
