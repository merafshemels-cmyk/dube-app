import { Router } from 'express';
import { authRateLimiter } from '../middlewares/rateLimiter.js';
import { validate } from '../middlewares/validate.js';
import { sendOtpSchema, verifyOtpSchema } from '../schemas/otpSchema.js';
import { sendOtp, verifyOtp } from '../controllers/otpController.js';

const router = Router();

router.post('/send-otp', authRateLimiter, validate(sendOtpSchema), sendOtp);
router.post('/verify-otp', authRateLimiter, validate(verifyOtpSchema), verifyOtp);

export default router;
