import { requestOtp as requestOtpService, verifyOtp as verifyOtpService } from '../services/otpService.js';
import asyncHandler from '../utils/asyncHandler.js';

export const sendOtp = asyncHandler(async (req, res) => {
  const { phone_number } = req.validated.body;

  const result = await requestOtpService(phone_number);

  res.json(result);
});

export const verifyOtp = asyncHandler(async (req, res) => {
  const { phone_number, otp_code } = req.validated.body;

  const result = await verifyOtpService(phone_number, otp_code);

  res.json(result);
});
